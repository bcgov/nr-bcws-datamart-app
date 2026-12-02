import { ChangeDetectionStrategy, Component, inject } from '@angular/core';
import { DataMartMarkdownComponent } from '../../components/datamart-markdown/datamart-markdown.component';
import { ApplicationStateService } from '../../services/application-state.service';

@Component( {
    selector: 'about-graphql-page',
    templateUrl: './about-graphql.page.html',
    styleUrl: './about-graphql.page.scss',
    changeDetection: ChangeDetectionStrategy.Eager,
    imports: [
        DataMartMarkdownComponent,
    ]
} )
export class AboutGraphqlPage {
    applicationStateService = inject( ApplicationStateService )

    readonly graphqlBaseUrl = new URL( this.applicationStateService.environment.GRAPHQL_BASE_URL, document.baseURI ).href.replace( /\/$/, '' )
}
